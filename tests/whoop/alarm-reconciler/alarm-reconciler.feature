Feature: The strap alarm always points at my next wake-up
  As the owner
  I want the strap's one-shot alarm re-armed for the next scheduled morning on every connect, sync and after it rings
  So that the alarm never drifts to the wrong day after a reconnect, reboot or clock reset

  Background:
    Given my schedule: Monday to Friday 06:30, Saturday and Sunday off

  Scenario: Friday night the next alarm is Monday
    When the time is Friday 21:00
    Then the next alarm to arm is Monday 06:30

  Scenario: Before this morning's alarm it is today's
    When the time is Tuesday 05:00
    Then the next alarm to arm is Tuesday 06:30

  Scenario: The strap already holds the right time
    Given the strap reports an armed alarm equal to the next occurrence in its own clock
    Then nothing is sent

  Scenario: The strap holds the wrong day
    Given the strap reports an alarm one day later than it should
    Then the exact next occurrence is armed

  Scenario: The alarm rang and the strap is disarmed
    Given the strap reports no active alarm
    Then the next occurrence is armed

  Scenario: The strap clock has drifted
    Given the strap clock is 90 seconds behind the phone
    Then the time armed is shifted into the strap's clock, and a strap alarm within a minute of that counts as correct

  Scenario: Not read yet
    Given the strap has not answered the read
    Then the app asks the strap first

  Scenario: Every alarm is off
    Given the strap still holds an alarm
    Then it is disarmed; if it holds none, nothing is sent
