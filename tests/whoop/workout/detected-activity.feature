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

  Scenario: A confirmed activity keeps its heart rate
    Given a 20 minute detected walk with strap samples averaging 121 and peaking at 134
    When I confirm what it was
    Then it is saved with average 121, peak 134 and its time in each zone

  Scenario: Changing the times uses the heart rate of the new times
    When I confirm a detection with shorter times
    Then only the strap heart rate inside those times is used

  Scenario: No strap data for those times
    When I confirm a detection the strap has no heart rate for
    Then the session is saved and its heart rate stays empty

  Scenario: Sessions saved earlier get their heart rate once
    Given non-lifting sessions saved without heart rate
    When the app starts after the update
    Then they get average, peak and zone time from the strap
    And a session that already has heart rate is not changed
    And strength sessions are left alone
    And this happens only once

  Scenario: Filling in heart rate never counts zone time twice
    Given a saved walk whose minutes average Zone 1 but touch Zone 2
    When its heart rate is filled in
    Then the zone totals are the same as before

  Scenario: The Zone 2 label shows my own zone
    Given my zones put Zone 2 at 118–134 bpm
    Then Progress shows "Zone 2 (118–134 bpm)"
    And the grey-zone check stays at 140 bpm, 130 in Reducing RHR
