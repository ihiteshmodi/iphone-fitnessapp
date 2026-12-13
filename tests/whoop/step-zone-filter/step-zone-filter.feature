Feature: One step-zone choice for the whole app
  As the owner
  I want the zones I pick on Steps & Zones (for example Z1 + Z2 only) to decide which steps count everywhere
  So that arm-swing steps in Zone 0 never inflate my totals, targets or history

  Background:
    Given a day with 10 steps at 72 bpm (Zone 0), 20 steps at 118 bpm (Zone 2) and 30 steps at 165 bpm (Zone 4)

  Scenario: All zones count until I choose
    Then the day's steps are 60

  Scenario: Z1 + Z2 only
    When I choose zones 1 and 2
    Then the day's steps are 20, on the dashboard, in the Reducing RHR target and in the stored daily total

  Scenario: Zone 0 left out
    When I choose zones 1 to 5
    Then the day's steps are 50

  Scenario: The choice is remembered
    When I choose zones 1 and 2 and reopen the app
    Then zones 1 and 2 are still chosen, and the Steps & Zones screen shows them ticked

  Scenario: At least one zone must stay chosen
    When I try to untick every zone
    Then the choice is refused
