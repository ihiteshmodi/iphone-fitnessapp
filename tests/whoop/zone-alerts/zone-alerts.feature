Feature: Zone changes are silent unless I ask
  As the owner
  I want crossing from one heart-rate zone to another to stay quiet by default
  So that my phone does not buzz or light up the lock screen on every Z1 <-> Z2 wobble

  Scenario: Both switches off (the default)
    When my heart rate crosses from Zone 1 to Zone 2 during a workout
    Then the in-app display changes, the phone does not vibrate and no zone-change banner is posted

  Scenario: Vibrate on zone change only
    Given "Vibrate on HR Zone Change" is on and "Wake Screen / Banner on HR Zone Change" is off
    When I cross into Zone 4
    Then the phone vibrates, but no zone-change notification is posted and no alert sound is played

  Scenario: Wake screen on zone change only
    Given "Wake Screen / Banner on HR Zone Change" is on and "Vibrate on HR Zone Change" is off
    When I cross into Zone 4
    Then a zone-change notification is posted as a time-sensitive banner, without a sound

  Scenario: Wake screen and vibrate both on
    Given both switches are on
    When I cross into Zone 4
    Then one time-sensitive banner is posted with the alert sound, and the phone is not vibrated a second time

  Scenario: Wake screen off keeps the live card silent
    Given "Wake Screen / Banner on HR Zone Change" is off
    When the live card refreshes at the start of the workout and every 15 seconds
    Then it is posted as a passive notification (no sound, no screen wake) and the in-app zone chip keeps following my heart rate

  Scenario: Timers are not affected
    Given both switches are off
    When a HIIT or Hold timer reaches a transition
    Then the strap still buzzes

  Scenario: The two switches are remembered
    When I turn them on in Defaults & Rules and reopen the app
    Then they are still on, and both start off on a new install
