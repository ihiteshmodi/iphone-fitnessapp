Feature: One night stays one night
  As the owner
  I want waking up in the night to stay inside that night's sleep
  So that my night starts when I first fell asleep and nothing I slept is thrown away

  The strap never records whether it is on the wrist, so every example has the wrist flag empty.
  A heartbeat on a strap not marked as removed means it was worn.

  Scenario: A short wake is part of the night and counts as awake
    Given I am asleep from 21:00 to 23:00, up from 23:00 to 23:16, then asleep from 23:16 to 05:00
    Then the night runs from 21:00 to 05:00
    And the 16 minutes are Awake

  Scenario: A long wake is part of the night but never counts as sleep
    Given I am asleep from 20:00 to 23:00, awake until 02:00, then asleep from 02:00 to 07:00
    Then there is one night from 20:00 to 07:00
    And the asleep total leaves out the 3 hours

  Scenario: Exactly 4 hours awake still joins
    Given two sleep blocks with exactly 4 hours awake between them
    Then they are one night

  Scenario: More than 4 hours awake does not join, the longest block wins
    Given two sleep blocks with 4 hours 05 minutes awake between them
    Then the longer block is the night

  Scenario: Strap off is not an awakening
    Given there is no heartbeat between two sleep blocks
    Then they are not joined

  Scenario: A strap marked as removed is not an awakening
    Given the strap is marked as not on the wrist between two sleep blocks
    Then they are not joined

  Scenario: A manual edit is not changed
    Given I edited the night by hand to 21:00 - 07:05
    When the night is worked out
    Then my edit is unchanged and its stages are built exactly as before

  Scenario: Awake time is left out of the night's readings
    Given I was awake in the middle of the night with a fast, different heartbeat
    Then night resting heart rate, heart rate variability, breathing rate and skin temperature ignore it
    And the sleep page shows that time as Awake and leaves it out of the night's signals

  Scenario: Awake time inside a night can still count as zone minutes
    Given my heart rate was in Zone 2 for 20 minutes while awake in the middle of the night
    Then those 20 minutes count as Zone 2 and the sleep around them does not
    But on a night I edited by hand zone counting skips the whole night as before

  Scenario: A sync during sleep does not freeze the night
    Given the strap synced at 04:25, so the night ends at 04:25
    When it syncs again at 07:00 with sleep until 05:04
    Then the night ends at 05:04

  Scenario: Without newer strap data the night is not worked out again
    Given a night that was worked out before I was up
    When nothing newer has arrived from the strap
    Then the night is unchanged

  Scenario: A night worked out after 13:00 is final
    Given a night that was worked out at 14:00 on its wake day
    When newer strap data arrives
    Then the night is unchanged

  Scenario: Working it out again never loses a night
    Given a night that was cut short by a sync
    When newer data arrives but the night itself can no longer be found
    Then the old result is kept

  Scenario: A half night I edited by hand is left alone
    Given a night that was cut short by a sync and that I then edited by hand
    When newer strap data arrives
    Then nothing about that day changes

  Scenario: Old nights are worked out again once, oldest first
    Given stored nights that were cut in two by wake-ups
    When the app starts after the update
    Then every automatic night with strap data is worked out again
    And a second app start does not work them out again

  Scenario: The one-time run never touches a manually edited day
    Given a day I edited by hand
    When the one-time run happens
    Then its window and readings are byte for byte the same

  Scenario: The one-time run keeps what it cannot work out
    Given a stored night with no strap data
    And a stored night older than the strap data that only half covers it
    When the one-time run happens
    Then both keep their stored result

  Scenario: A nap is suggested
    Given the strap's wrist flag is empty
    And I lie still with a low heart rate for 40 minutes at 14:00
    Then exactly one nap is suggested
    And dismissing it keeps it dismissed after the next sync

  Scenario: Sleep inside the night is not offered as a nap
    Given I woke up once during the night
    Then no nap is suggested for the hours I slept after waking
