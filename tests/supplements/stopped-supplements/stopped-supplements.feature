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
