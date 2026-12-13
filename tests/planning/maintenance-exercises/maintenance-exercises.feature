Feature: Maintenance / Cardio / Mobility exercises
  As the lifter I want exercises like StairMaster or Cobra Stretches that are done and checked off, not progressed,
  so that they sit in my plan without ever raising "stagnant" or "declining" warnings.

  Scenario: A third exercise type exists and is saved
    When I add "StairMaster" as a Maintenance exercise measured in minutes
    Then the library shows it as Maintenance, measured in minutes

  Scenario: A planned StairMaster 15 min is a done-or-not check
    Given "StairMaster" is planned on a day as 1 set of 15 minutes
    When I open it
    Then the aim reads "Maintain: 15 min"
    And there is no trend, no PR banner and no clean-form question

  Scenario: Cobra Stretches 3 x 30 s never turns into a declining warning
    Given "Cobra Stretches" is planned as 3 sets of 30 seconds
    And I logged 30, 20 and 10 seconds on three earlier days
    Then its trend is "Not tracked"
    And no key-lift stalled or dropping insight names it

  Scenario: Checking it off records the planned amount with a timestamp
    When I mark one set of "Cobra Stretches" done at 09:41
    Then a set with weight 0 and 30 reps is logged with that time

  Scenario: A database from before this feature accepts the new type
    Given a database whose exercises table only allows weightlifting and calisthenics
    When it is opened
    Then Maintenance exercises can be saved and every existing exercise, set and plan entry is still there
