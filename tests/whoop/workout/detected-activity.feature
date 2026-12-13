Feature: Activity Detected - what were you doing?
  As the lifter I want to say what an auto-detected heart-rate rise was,
  so that a walk after a meal is not logged as a workout.

  Scenario: Pick what it was
    Given the app detected a heart-rate rise and asks "Activity Detected - what were you doing?"
    Then I can choose Post-Meal Walk, Casual Walk, Cardio / Run, Strength, Cycling, Sports or Ignore

  Scenario: A post-meal walk counts but is not a workout
    When I choose Post-Meal Walk
    Then its time still counts toward Zone minutes, steps and Strain
    And it does not appear in the workout history or the logged-sessions list

  Scenario: Other choices become normal sessions
    When I choose Strength, Cycling, Cardio / Run, Sports or Casual Walk
    Then a session of that name is saved and listed in the workout history

  Scenario: Ignore
    When I choose Ignore
    Then the detection is dismissed and nothing is saved
