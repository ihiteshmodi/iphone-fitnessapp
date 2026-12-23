Feature: Live Workout Session, Set Timestamps, Dual-Mode HIIT Haptics, and AutoWorkoutDetector

  As the owner running lifting and cardio sessions in LiveContainer with a WHOOP 5.0 band
  I want live 0x03 HR sessions with editable start/end times, per-exercise HR correlation via set timestamps, throttled UNUserNotificationCenter zone updates (no ActivityKit), Dual-Mode HIIT haptics (0x13/0x4F with 10s hysteresis), and reviewable AutoWorkoutDetector proposals
  So workouts, interval triggers, and unlogged HR spikes work reliably on sideloaded hardware and remain 100% editable.

  Scenario: WorkoutSessionService toggles 0x03 live HR, correlates per-exercise HR from set timestamps, and recomputes stats when end_ts is edited backward
    When I start a lifting session at t=1000, log Bench Press sets at t=1200..1500, and accidentally stop the session late at t=7000 before editing end_ts back to t=3600
    Then starting and stopping emit 0x03 live HR frames, Bench Press correlates peak/mean HR over its set window, and editing end_ts to 3600 recomputes session HR/zones/strain strictly over 1000..3600

  Scenario: DualModeHiitEngine triggers 0x13 Gen5 / 0x4F Gen4 haptics on time intervals and HR thresholds with a 10-second hysteresis cooldown
    When running HR-Threshold HIIT (high=172 bpm, low=130 bpm) on Gen5
    Then crossing >=172 bpm emits a 0x13 haptic frame and flips to recovery, a rapid fluctuation 4 seconds later is suppressed by the 10s cooldown, and dropping <=130 bpm after >=10s emits a 0x13 haptic frame to start the next round

  Scenario: AutoWorkoutDetector detects >=12m elevated HR bouts, bridges <=15m unrecovered pauses, rescues low-wrist-motion cycling via +25 bpm onset, and skips already-saved workouts
    When 1 Hz HR has a 20-min stationary cycling bout with low wrist motion (<0.15g) but a +32 bpm 3-minute cardiac onset, and another bout overlapping a saved workout
    Then the cycling bout is proposed in activity_suggestions without auto-creating a workout, the overlapping bout is suppressed, and accepting an edited proposal creates a clean workout session

  Scenario: DailyWorkoutHistoryService builds daily workout sessions with timestamps, exercises, HR curve, and Zone 0–5 breakdowns
    Given 2026-11-26 has logged Bench Press and Row sets with timestamps in set_logs plus 1 Hz WHOOP HR samples across the session window
    When DailyWorkoutHistoryService queries availableDates and history on 2026-11-26
    Then 2026-11-26 appears in availableDates, and the returned session includes both exercises, timestamps, HR curve points, and non-zero HR zone breakdowns

  Scenario: HIIT remembers last-used time and HR settings across launches and edits saved presets in place without deleting them
    Given last-used HIIT settings of Time mode 10s work / 10s rest × 6 rounds with HR 164 / 122 bpm
    When saved via AppDefaultsStore.saveLastUsedHiitSettings and reloaded, and an existing preset is edited via upsertHiitPreset
    Then lastUsedHiitSettings restores 10s/10s × 6 and 164/122 bpm, and the edited preset updates in place without deleting or duplicating rows

  Scenario: Active workout Hero Card tints by HR Zone 0–5 and throttles Lock-Screen notification to Zone transitions and every 15 seconds
    Given an active workout session with HR zones [100, 120, 140, 160, 175] and weekly Zone 2 progress of 24 / 150 min
    When live HR reads 128 bpm at elapsed 32:10 (t=1000), holds 129 bpm at t=1006, shifts to 162 bpm (Zone 4) at t=1008, and holds 164 bpm until t=1023
    Then at t=1000 the Hero Card shows emerald green Zone 2 ("ZONE 2 · AEROBIC"), "128" BPM, and Lock-Screen title "🟢 128 BPM — ZONE 2 (AEROBIC)" with subtitle "Target: 24/150m · Elapsed 32:10"
    And the Lock-Screen notification is suppressed at t=1006, fires immediately on the Zone 4 transition at t=1008 ("🟠 162 BPM — ZONE 4 (THRESHOLD)"), and refreshes again 15 seconds later at t=1023



  Scenario: Numbered exercise pins on the history heart-rate curve
    Given a workout where Bench's last set is at +900 s and Row's only set at +300 s
    Then the list and the curve number Row 1 and Bench 2, each pin at the exercise's last set
    And an old workout logged without times shows no pins and no numbers

  Scenario: Timed Hold in the Activity timer
    Given the HIIT button is now called Activity and offers HIIT Time, HIIT HR and Timed Hold
    When I start a Timed Hold of 4 sets with a 20 s get-ready and a 30 s hold
    Then the strap buzzes when the countdown starts, when each hold begins, when each hold ends and (long) when the last set ends
    And presets saved before Timed Hold still load with a 20 s get-ready

  Scenario: One live heart-rate banner shows above every tab, only while a workout is active and only on the tabs I chose
    Given Workout is on and Body, Diet, Progress and More are off (the starting choice)
    When a workout is active and I open the Workout tab
    Then the banner shows the live BPM, the zone and the elapsed time at the top
    And it is not shown on the Body, Diet, Progress or More tabs
    When I switch Body on and open the Body tab
    Then the banner shows there too
    When I finish the workout
    Then the banner is gone from every tab

  Scenario: No active workout means no banner, whatever the choices
    Given all five switches are on and no workout is active
    Then no tab shows the banner

  Scenario: The switches in Profiles & Defaults and the banner use the same stored keys
    Given a workout is running and the Diet and Body switches are on
    Then the banner shows on Diet and on Body
    When I turn Diet off in Profiles & Defaults and open the Diet tab
    Then Diet shows no banner without restarting the app, and Body (still on) does
    And the switches are stored under app_default.hr_banner.workout, .body, .diet, .progress and .more, written and read through one key function
