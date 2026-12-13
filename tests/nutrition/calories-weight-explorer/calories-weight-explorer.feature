Feature: Calories & Weight explorer
  As the lifter I want calories and body weight on one scrubbable chart,
  so that I can see how what I ate lines up with how my weight moved.

  Scenario: Next-Day weight
    Given 7 days of calories and weigh-ins
    When Next-Day is on and I drag to Tuesday
    Then SELECTED shows Tuesday's kcal and Wednesday morning's weight

  Scenario: Same-Day weight
    When Next-Day is off and I drag to Tuesday
    Then SELECTED shows Tuesday's kcal and Tuesday's weight

  Scenario: Each line is scaled on its own
    Then calories (kcal) and weight (kg) are each stretched between their own lowest and highest value, so both fill the chart

  Scenario: Switch lines on and off
    Given Total kcal, Planned kcal, Extra kcal and Weight kg each have a checkbox
    When I tick only Total kcal and Weight kg
    Then only those two lines are drawn, and the calorie scale follows the calorie lines that are on

  Scenario: Dots on extra days
    When Extra kcal is on
    Then a dot marks each day extra food was logged

  Scenario: The first weigh-in of a day is the morning weight
    Given two weigh-ins on one day
    Then the earlier one is the day's weight
