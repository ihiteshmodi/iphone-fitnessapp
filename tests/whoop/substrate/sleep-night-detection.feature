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
