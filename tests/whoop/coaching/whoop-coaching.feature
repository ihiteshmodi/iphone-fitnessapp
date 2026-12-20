Feature: 3-Layer WHOOP Coaching & Mode Override Engine

  As the owner training across General Health and 90-day specialization blocks (Maximizing VO2 Max, Maximizing HRV, Reducing RHR)
  I want static Layer 1 tips, General Health baseline checks (Zone 2, Gray-Zone, 80/20, +5% cap, 1:2 spacing, 3h lifting benchmark, Red recovery context override, dynamic sleep need -> target bedtime), and Layer 3 mode overrides
  So daily recovery, cardio volume, and sleep targets adapt without orthosomnia or false-positive Red alarms.

  Scenario: Red Recovery Context Override keeps normal strain on late-meal/poor-sleep single Red day, but recommends a deload on 3+ consecutive Red days
    When today's recovery is Red (28%) after a 2.1h meal-to-sleep gap with normal yesterday strain (9.5) and 1 Red day
    Then keepNormalStrainOverride is true and deloadRecommended is false
    When consecutiveRedDays reaches 3
    Then keepNormalStrainOverride is false and deloadRecommended is true

  Scenario: Dynamic Sleep Need scales by day load, credits valid naps, and computes Target Bedtime backward from Wake Time
    When today is an endurance cardio day (8.0h base) with 0.5h sleep debt, a valid 30m nap before 13:00, and targetWakeHm "07:00"
    Then net tonight sleep need is 8.0h and targetBedtimeHm is "23:00"

  Scenario: Mode A (Maximizing VO2 Max), Mode B (Maximizing HRV), and Mode C (Reducing RHR) apply their exact overrides
    When Mode A is active with Anaerobic Battery limiter, 55 min >85% HRmax, and 450 min total weekly cardio
    Then split target is 60/30/10, 50-min >85% target is met, and the 7h (420m) weekly cardio ceiling warning fires
    When Mode B is active with a 120-min Zone 3-5 long endurance run at 152 bpm
    Then Gray-Zone warning is suppressed on the long run and the 4-Day Post-Endurance Rebound Tracker evaluates Day 1..4 status
    When Mode C is active with 3,800 steps vs 11,200 steps and a failed noon caffeine check in Microcycle Week 2 vs Week 3
    Then easy cardio duration scales 40m (<5k) -> 0m + 30m secondary (>10k) at 110-130 bpm, caffeine cutoff flags, and microcycle multiplier shifts 1.10x (Wk2) -> 0.50x Zone-2-only deload (Wk3)

  # Round 4 / T13: the rules are fed from real sessions, and a deload is only ever recommended.
  # Wednesday 2026-12-16 is "today" in the examples below; a "heavy leg day" is a lifting day with 6 or more working leg sets.

  Scenario: Hard days on back-to-back days break the 1:2 spacing rule
    Given Monday 2026-12-14 has intervals (kind intervals, 12 min in Zone 4-5) and Tuesday 2026-12-15 has a run with strain 15.2
    When the dashboard is built for 2026-12-16
    Then backToBackHardDays is true and the "Order & 1:2 load spacing" row is amber
    And with Tuesday replaced by a 40 min easy walk (strain 6.1) the row is green

  Scenario: A lift and a run less than 3 hours apart on the same day
    Given Tuesday 2026-12-15 has a lifting session ending at 07:30 and a run starting at 09:00
    Then sameDayCardioLiftingGapHours is 1.5 and the spacing row is amber
    And with the run starting at 12:30 the gap is 5.0 hours and the row is green

  Scenario: Intervals close to a heavy leg day are flagged in the same rules card
    Given Monday 2026-12-14 has 5 squat sets and 3 Romanian deadlift sets, and Tuesday 2026-12-15 has an intervals session
    Then intervalNearHeavyLegDay is true and the "Intervals away from heavy leg days" row is amber
    And with the heavy leg day on Friday 2026-12-11 (4 days before the intervals) the row is green
    And with only 3 leg sets on Monday (not a heavy leg day) the row is green
    And an easy 45 min walk on Tuesday never triggers the rule

  Scenario: Hard training too close to bed uses the one cutoff from App Defaults
    Given last night's sleep started at 23:00 and a hard session ended at 20:45, and the Diet cutoff is 2.5 hours
    Then hardTrainingToSleepHours is 2.25 and hardTrainingTooLateWarning is true
    And with the session ending at 20:15 (2.75 hours) there is no warning, using the same cutoff the Diet check-in uses

  Scenario: Block week, rest days and long endurance come from the real sessions
    Given the last deload set was logged 2026-11-09, a long endurance run on 2026-12-11 and no cardio since
    When the dashboard is built for 2026-12-16
    Then trainingBlockWeek is 6, daysSinceLongEndurance is 5 and consecutiveCardioRestDays is 4 (12-12 to 12-15; today is not counted until it is over)
    And with no deload ever logged the block week counts from the first logged training day

  Scenario: Week 5 since the last deload recommends a deload, and nothing starts by itself
    Given the last deload was 4 weeks ago, so this is training block week 5 and the scheduled deload is 5 weeks
    Then deloadRecommended is true and the banner says "Deload recommended" with "Turn on deload" and "Not now"
    And Deload Mode stays off and workout targets keep the planned weights and reps
    When I tap "Turn on deload" Deload Mode is on and targets scale
    And with Deload Mode already on the banner is not shown

  Scenario: 3+ consecutive Red days recommend a deload but never switch Deload Mode on
    Given recovery was Red (28%, 31%, 22%) for three days
    Then deloadRecommended is true and the Red headline says "Rest / Deload recommended"
    And the Deload Mode setting is still off and workout targets are unchanged

  Scenario: The scheduled deload is always between 4 and 6 weeks
    Given the engine is asked for a scheduled deload of 3 weeks, 5 weeks and 8 weeks
    Then it uses 4, 5 and 6 weeks, and block week 3 does not recommend while block week 4 does for a 4-week schedule
    And Settings -> App Defaults offers 4 to 6 weeks and a saved 3 or 8 is read back as 4 or 6

  Scenario: No training data never shows a green tick
    Given no sessions and no sets were logged in the last 14 days
    Then the spacing, same-day and "Intervals away from heavy leg days" rows read "Not enough data" in a muted tone, not a green tick
    And one logged training day is still not enough data for a spacing check
