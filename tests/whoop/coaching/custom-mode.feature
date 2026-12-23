Feature: Progress mode "Custom"

  As the owner I set my own two zone slots and weekly targets,
  so that the Workout cards, sheets, live line, lock screen and Progress follow my plan.

  # Round 6 / T9: slots, targets and presets

  Scenario: Custom starts at Zones 2–3 = 180 min and Zones 4–5 = 30 min
    Given Custom has never been set up
    Then slot 1 is Zone 2–3 with 180 min and slot 2 is Zone 4–5 with 30 min

  Scenario: Presets
    Then "Max Cardiovascular Health" sets Zone 2 = 150 and Zone 4–5 = 30
    And "Full Optimization" sets Zone 1–3 = 300 and Zone 4–5 = 60

  Scenario Outline: A bad setup is refused and the saved one is kept
    When I save <setup>
    Then saving is refused with "<message>"

    Examples:
      | setup                       | message                                  |
      | a target of 0               | Target must be 1 to 2000 minutes         |
      | a target of 2001            | Target must be 1 to 2000 minutes         |
      | from-zone 3 to-zone 2       | From-zone cannot be above to-zone        |
      | slots 1–3 and 3–5           | The two slots cannot share a zone        |

  Scenario: The setup is remembered when switching modes
    Given Custom is Zone 1–3 = 300 and Zone 4–5 = 60
    When I switch to Health and save Profile & Defaults
    Then Health shows Zone 2 = 150 and Zone 4–5 = 50
    And switching back to Custom shows Zone 1–3 = 300 and Zone 4–5 = 60

  Scenario: Cards and Progress use the slot title, range and target
    Given Custom is active with Zone 1–3 = 300 and 42 minutes in those zones this week
    Then the Workout card reads "Zone 1–3" and "42/300m · 258m left"
    And the Progress rule line reads "Zone 1–3 (100–159 bpm)" 42/300m

  Scenario: A range that is not 7 days scales the target
    Given a slot target of 300 min
    When the sheet shows a 10-day range
    Then the target is 429 min

  Scenario: Zone 1 counts only inside logged or confirmed sessions
    Given a slot that includes Zone 1
    And 20 minutes of Zone 1 heart rate during a logged session and 30 minutes outside any session
    Then only the 20 session minutes count

  # Round 6 / T10: safety switches (D7, D8, D9, D20, D21)

  Scenario: Every switch starts off and the ceiling starts at 140 bpm
    Given a new Custom mode
    Then no switch is on and the grey-zone ceiling is 140 bpm
    And saving Profile & Defaults keeps the switches and the ceiling

  Scenario: All off shows only the two target lines
    Given every switch is off, three Red days, a drifting easy run, heavy cardio, hard days back to back and late caffeine
    Then there are no warnings, no coaching notes and no deload banner

  Scenario: The grey-zone switch
    Given the grey-zone switch is on at 140 bpm and an easy session averaged 146
    Then its line reads "1 session(s)"
    And with the switch off there is no line and no warning

  Scenario Outline: Each switch turns on its own check
    When only <switch> is on
    Then <effect>

    Examples:
      | switch                       | effect                                            |
      | 80/20 split + 5% weekly cap  | a jump in weekly cardio over 5% is flagged        |
      | 1:2 load spacing             | back-to-back hard days are flagged                |
      | intervals away from leg days | an interval near a heavy leg day is flagged       |
      | Red Recovery override        | 3 Red days suggest a deload                       |
      | >85% HRmax 3×/week           | Slot 2 ticked minutes are checked against its target |
      | aerobic ceiling              | more than 7 h of cardio is flagged                |
      | 10K limiter split            | the 10K limiter's split is shown                  |
      | long run not grey zone       | a 120 min long run at 152 bpm is not counted      |
      | 4-day HRV rebound            | the rebound stage is tracked                      |
      | more than 2 rest days        | a flush alert shows                               |
      | step-scaled 110–130 bpm      | easy minutes follow today's steps                 |
      | caffeine ≤100 mg before 12   | late caffeine is flagged                          |
      | 3-week cycle                 | week 3 suggests half volume, targets unchanged    |

  Scenario: Switches never change targets and never touch built-in modes
    Given every switch is on with a ceiling of 100 bpm
    Then the slot targets are unchanged
    And Health, VO2 Max, Max HRV and Reduce RHR evaluate exactly as with every switch off

  Scenario: A ceiling outside 80–220 bpm is refused
    When I save a grey-zone ceiling of 60
    Then saving is refused with "Gray-zone ceiling must be 80 to 220 bpm"
