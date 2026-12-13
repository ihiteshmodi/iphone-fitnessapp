Feature: WHOOP Dashboard, Recovery/Sleep, Longevity & Coaching Presenter

  As the iPhone owner viewing my WHOOP 5.0 metrics across Body, Workout, Diet, Progress, and More
  I want a pure Swift presenter assembling the Recovery-Strain-Sleep 3-hoop triad, 4 contributor sparklines, 4-stage sleep & naps, weekly Longevity (VO2 Max, Fitness Age, Vitality, Body Age), and 4-Mode Coaching + CTL/ATL series
  So every SwiftUI screen stays thin and renders real historical + live 1 Hz telemetry cleanly.

  Scenario: 3-hoop triad orders Recovery (0-100%, left), Strain (0.0-21.0, middle), and Sleep (hours/%, right) and computes Longevity & Coaching
    Given 20 days of WHOOP metric_series history and body measurements with Waist in fitness.sqlite
    When WhoopDashboardPresenter builds the snapshot for 2026-11-26
    Then the triad hoops are ordered ["Recovery", "Strain", "Sleep"] with Recovery in 0..100%, Strain in 0..21, and Sleep showing hours and efficiency
    And the Recovery detail includes 4 contributor sparklines, 4-stage sleep breakdown, target bedtime, and pending nap/workout proposals
    And the Longevity snapshot computes Nes VO2 Max, Fitness Age, Body Age, and 0-100 Vitality
    And the Coaching snapshot computes 4-mode evaluation, 3h lifting benchmark, and CTL vs ATL trend points

  Scenario: Selecting a day with daytime Strain only and zero overnight data binds header to selected date and shows — for Recovery and Sleep instead of stale prior-day scores
    Given 2026-11-26 has readiness 51% and tst_min 467m while 2026-11-27 has strain 12.6 and steps 7841 with no overnight metrics
    When WhoopDashboardPresenter builds the snapshot for 2026-11-27
    Then scoredRecoveryDayId equals "2026-11-27", Strain shows "12.6", and Recovery and Sleep show "—"

  Scenario: Midnight-relative sleep_onset_sec never leaks as a 1969 Unix epoch timestamp
    Given 2026-11-26 has sleep_onset_sec -22980 in metric_series and onset_ms 1795622820000 in day_result.window_json
    When WhoopDashboardPresenter builds the snapshot for 2026-11-26
    Then sleep.onsetSec equals 1795622820 (a valid 2026 Unix epoch, never negative)


  Scenario: Tapping the Zone 2 or Zone 4–5 weekly card lists where the minutes came from
    Given a walk outside workouts, a Cycling ride and a Rowing session logged without strap data this week
    When I tap the Zone 2 card
    Then I see each date, workout name (or "Outside workouts"), average and peak heart rate and minutes in the zone
    And the minutes add up to exactly the number on the card
