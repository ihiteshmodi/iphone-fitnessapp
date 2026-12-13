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

  Scenario: Total, Planned and Extra lines
    When the calorie mode is Total / Planned / Extra
    Then the three calorie lines share one scale, so Extra stays small next to Total

  Scenario: Extra-only against weight
    When the calorie mode is Extra only
    Then only the extra calories are drawn against weight, scaled on their own, with a dot on each day extra food was logged

  Scenario: The first weigh-in of a day is the morning weight
    Given two weigh-ins on one day
    Then the earlier one is the day's weight
