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
