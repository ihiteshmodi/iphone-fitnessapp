Feature: Keep my edited set values until I save them
  As the owner
  I want the reps or hold seconds I edited to stay put if I leave the screen or lock the phone
  So that changing Floor Pike Hold from 30 s to 15 s is not lost before I finish the set

  Scenario: An edit survives leaving the screen
    Given I change set 2 of Floor Pike Hold to 15 seconds and do not save
    When I come back to the exercise
    Then the sets show what I edited

  Scenario: Saving clears the draft
    When I save the sets
    Then the next visit starts from the step's target again

  Scenario: A new step starts clean
    Given the step graduated
    Then the draft for the old step is gone and the new step starts from its target

  Scenario: A draft belongs to one step
    Given a draft for step 1 exists
    When the active step is 2
    Then step 2 shows no draft

  Scenario: Holding the plus or minus button keeps changing the value
    When I hold minus on Floor Side Plank at 60 seconds
    Then the value falls one by one, then faster the longer I hold, until I let go or reach zero
