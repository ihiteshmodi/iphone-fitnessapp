Feature: Zone changes are silent unless I ask
  As the owner
  I want crossing from one heart-rate zone to another to stay quiet by default
  So that my phone does not buzz or light up the lock screen on every Z1 <-> Z2 wobble

  Scenario: Both switches off (the default)
    When my heart rate crosses from Zone 1 to Zone 2 during a workout
    Then the in-app display changes, the phone does not vibrate and no zone-change banner is posted

  Scenario: Vibrate on zone change only
    Given "Vibrate on HR Zone Change" is on
    When I cross into Zone 4
    Then the lock-screen card is updated with the alert sound, which vibrates

  Scenario: Wake screen on zone change only
    Given "Wake Screen / Banner on HR Zone Change" is on
    When I cross into Zone 4
    Then the lock-screen card is updated without a sound

  Scenario: Timers are not affected
    Given both switches are off
    When a HIIT or Hold timer reaches a transition
    Then the strap still buzzes

  Scenario: The two switches are remembered
    When I turn them on in Defaults & Rules and reopen the app
    Then they are still on, and both start off on a new install
