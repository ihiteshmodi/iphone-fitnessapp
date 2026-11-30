Feature: Configurable weekly window for HR zones, 80/20 split, progression cap, and strength hours
  As Hitesh reviewing weekly cardio and strength targets
  I want weekly totals to follow a strict Mon–Sun calendar week by default, or Sun–Sat / Rolling N Days when chosen
  So Monday starts fresh instead of mixing last week's workouts into this week's targets

  Scenario: Strict Mon–Sun calendar week excludes prior-week workouts and compares +5% against full prior Mon–Sun week
    Given Weekly Window is configured as Calendar Week starting Monday
    And a cardio session of 60 minutes in Zone 2 was logged on Friday 2026-11-27
    And a cardio session of 40 minutes in Zone 2 was logged on Monday 2026-11-30
    And 20 lifting sets were logged on Monday 2026-11-30 vs 30 sets on Thursday 2026-11-26
    When weekly metrics are evaluated on Wednesday 2026-12-02
    Then the active window spans 2026-11-30 through 2026-12-06 with cycle key "2026-CW-2026-11-30"
    And weekly Zone 2 minutes equal 40 and prior-week cardio minutes equal 60
    And weekly lifting minutes count only the 20 sets inside 2026-11-30..2026-12-02

  Scenario: Calendar week starting Sunday shifts boundaries to Sunday through Saturday
    Given Weekly Window is configured as Calendar Week starting Sunday
    When the window is resolved on Monday 2026-11-30
    Then the active window spans Sunday 2026-11-29 through Saturday 2026-12-05
    And the prior week spans Sunday 2026-11-22 through Saturday 2026-11-28

  Scenario: Rolling N-day window sums the trailing N days and compares against the preceding N days
    Given Weekly Window is configured as Rolling 10 Days
    And a cardio session of 45 minutes in Zone 2 was logged on 2026-11-22
    And a cardio session of 30 minutes in Zone 4 was logged on 2026-11-30
    When weekly metrics are evaluated on 2026-11-30
    Then the active window spans 2026-11-21 through 2026-11-30
    And weekly Zone 2 minutes equal 45 and weekly Zone 4–5 minutes equal 30
