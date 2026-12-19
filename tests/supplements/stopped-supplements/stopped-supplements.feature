Feature: Remember why I stopped a supplement
  As the owner
  I want to mark a supplement as stopped, with the reason
  So that when it comes up again in a plan or a day's log I am reminded why I stopped

  Scenario: Mark a supplement as stopped with a reason
    Given Gokshura is in the food library
    When I mark it as stopped on 2026-11-10 with the reason "caused acidity"
    Then it is remembered as stopped on 2026-11-10 with that reason

  Scenario: The reason is optional
    When I mark Cinnamon as stopped without a reason
    Then it is remembered as stopped with an empty reason

  Scenario: A previously stopped supplement is flagged where it appears again
    Given Gokshura was stopped
    When it is added to a diet plan or shows in a day's log
    Then it carries a "Previously Stopped" badge, and tapping it shows the saved reason

  Scenario: The badge shows on every row where the supplement appears, and tapping it opens a small sheet
    Given Gokshura was stopped on 2026-10-02 with the reason "stomach upset"
    Then an amber "Previously Stopped" chip shows on its row in Foods, in Your supplements, in the Plan Builder and in Diet Today
    When I tap the chip
    Then a small sheet shows "Stopped on 2 Oct 2026" and "Reason: stomach upset"

  Scenario: A stopped supplement with no saved reason says so
    Given Cinnamon was stopped without a reason
    When I tap its chip
    Then the sheet shows the stop date and "No reason saved."

  Scenario: A supplement that was never stopped shows no chip
    Given Cinnamon was never marked as stopped
    Then no "Previously Stopped" chip shows on any of its rows

  Scenario: Marking it again replaces the old note
    Given Gokshura was stopped on 2026-11-10
    When I mark it as stopped on 2026-12-01 with "still acidic"
    Then only the newer date and reason are kept

  Scenario: Starting it again clears the flag
    Given Gokshura was stopped
    When I clear the stopped mark
    Then it no longer carries the badge

  Scenario: Deleting the food removes its mark
    Given Gokshura was stopped
    When I delete Gokshura from the library
    Then its stopped mark is gone

  Scenario: An old database upgrades
    Given a database from before this feature
    When it opens
    Then it has the stop table and keeps all its data
