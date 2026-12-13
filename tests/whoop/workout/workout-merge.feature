Feature: Merge accidentally split workouts
  As the lifter I want two workouts started a few minutes apart to become one,
  so that one training session is not recorded as two shorter ones.

  Scenario: The second session offers a merge when it starts under 10 minutes after the first ends
    Given a workout 10:00-10:03 and another 10:04-11:00
    When I stop the second one
    Then the banner "Merge Split Workout?" offers to merge it with the first

  Scenario: Ten minutes or more apart is two workouts
    Given a workout 10:00-10:03 and another starting 10:13
    Then no merge is offered

  Scenario: Merge from Workout History
    Given two adjacent sessions on a day in Workout History
    When I choose "Merge with Adjacent Workout"
    Then there is one session from 10:00 to 11:00 holding both sessions' exercise logs
    And its heart rate, zone minutes and Strain are recalculated from the strap's heart rate over the whole span

  Scenario: Exercises are ordered by completion time
    Given Squat was completed at 10:02 and Row at 10:15
    Then the merged workout lists Squat 1 and Row 2
