Feature: A short wake in the night does not split the night
  As the owner
  I want waking up for 30 to 45 minutes in the middle of the night to stay inside one night's sleep
  So that the first half of a night is not thrown away

  How long a wake can be before the night splits is in substrate/sleep-night-detection.feature.

  Scenario Outline: Two sleep bouts with a short awake gap become one night
    Given I sleep from 21:00 to 01:00, am awake for <gap> minutes with the strap on, then sleep until 05:00
    Then the night runs from 21:00 to 05:00, with the gap counted as awake time inside it

    Examples:
      | gap |
      | 30  |
      | 45  |

  Scenario: Taking the strap off is not an awakening
    Given the strap is off for 40 minutes between two bouts
    Then the bouts are not joined
