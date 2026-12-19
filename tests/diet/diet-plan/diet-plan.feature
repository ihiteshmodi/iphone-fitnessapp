Feature: The daily diet plan
  As the lifter I eat the same plan every day. I want to write it once, change it from a date, and never lose what earlier days looked like.

  Scenario: A plan is a list of foods in meals
    Given a plan from 2026-10-01 with Morning: Oats 50 g, and Dinner: Rice 150 g and Lentils 60 g
    When I read the plan for 2026-10-05
    Then I get the meals Morning and Dinner in that order, with each food and quantity in order

  Scenario: The plan in force on a day is the newest one that started on or before it
    Given a plan from 2026-10-01 and another from 2026-10-20
    Then 2026-10-19 uses the first plan and 2026-10-20 uses the second
    And 2026-10-30, a future day, uses the second
    And 2026-09-30, before any plan, has no plan

  Scenario: Changing the plan from a date never rewrites earlier days
    Given a plan from 2026-10-01 with Oats 50 g
    When I change Oats to 80 g starting 2026-10-26
    Then 2026-10-25 still has Oats 50 g
    And 2026-10-26 and later have Oats 80 g

  Scenario: A change made on the date a plan starts edits that plan in place
    Given a plan from 2026-10-26
    When I change an item starting 2026-10-26 and then change another starting 2026-10-26
    Then there is still one plan from 2026-10-26 holding both changes

  Scenario: Adding, removing and moving items
    Given a plan from 2026-10-26
    When I add Lentils 60 g to Dinner starting 2026-10-26
    Then the plan from 2026-10-26 has Lentils 60 g in Dinner
    And removing it takes it out again
    And moving Oats to the meal Brunch puts it under Brunch

  Scenario: An item can have a cycle
    Given an item with the cycle 2 weeks on and 1 week off from Monday 2026-10-26
    Then the plan keeps the cycle with the item
    And copying the plan to a new date keeps it

  Scenario: The same food cannot appear twice in one meal
    Given Oats is in Morning
    When I add Oats to Morning again
    Then it is rejected with "Oats is already in Morning"
    And Oats in Dinner as well is fine

  Scenario: Removing the plan that starts on a date lets the earlier plan apply again
    Given a plan from 2026-10-01 and another from 2026-10-20
    When I remove the plan from 2026-10-20
    Then 2026-10-25 uses the plan from 2026-10-01

  Scenario Outline: A plan item must be valid
    When I add an item with <field> <value>
    Then it is rejected with "<message>"

    Examples:
      | field    | value        | message                       |
      | quantity | 0            | Enter a quantity above 0      |
      | meal     | empty        | Give the meal a name          |
      | food     | not in library | That food is not in the library |

  Scenario: A new meal can go between two meals, from the day it is added
    Given the plan from 2026-11-01 has Brunch then Dinner
    When I add Lentils to a new meal "Mid-meal" placed second, from 2026-11-19
    Then from 2026-11-19 the meals are Brunch, Mid-meal, Dinner
    And 2026-11-18 still has Brunch then Dinner

  Scenario: Meals can be moved, keeping the foods inside each meal in order
    Given the plan from 2026-11-01 has Brunch (Oats, Rice) then Dinner (Lentils)
    When I move Dinner to the top from 2026-11-19
    Then from 2026-11-19 the meals are Dinner, Brunch with Oats still before Rice
    And moving a meal that is not in the plan says "That meal is not in the plan"

  Scenario: Renaming a meal in the Active Diet keeps its items and changes only days from the chosen date on
    Given the plan from 2026-11-01 has Brunch (Oats, Rice, Lentils) then Dinner (Rice)
    And Oats in Brunch was ticked as eaten on 2026-11-19
    When I rename Brunch to "Lunch" from 2026-11-19
    Then from 2026-11-19 the meals are Lunch (Oats, Rice, Lentils) then Dinner, in the same place
    And 2026-11-18 still has Brunch with its three items
    And Oats in Lunch is still ticked as eaten on 2026-11-19

  Scenario: Renaming a meal moves its default time to the new name when the new name has none
    Given the default time of "Brunch" is 12:30 the owner has set no default time for "Lunch"
    When I rename Brunch to "Lunch" in the Active Diet
    Then the default time of "Lunch" is 12:30
    And "Brunch" still has its default time while a saved plan or an earlier day uses it

  Scenario: Renaming keeps a default time the new name already has
    Given the default time of "Brunch" is 12:30 and of "Lunch" is 13:45
    When I rename Brunch to "Lunch" in the Active Diet
    Then the default time of "Lunch" is still 13:45

  Scenario Outline: A meal rename must be valid, and a refused rename changes nothing
    Given the plan from 2026-11-01 has Brunch (Oats) then Dinner (Rice)
    When I rename <meal> to "<new name>" from 2026-11-19
    Then it is rejected with "<message>"
    And the plan and the default times are unchanged

    Examples:
      | meal    | new name | message                          |
      | Brunch  |          | Give the meal a name             |
      | Brunch  | dinner   | Dinner is already in this plan   |
      | Snack   | Lunch    | That meal is not in the plan     |
