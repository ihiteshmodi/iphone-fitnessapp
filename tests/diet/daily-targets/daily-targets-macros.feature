Feature: Protein, Carbohydrates and Fat show a bar against the plan, like Fiber

  Who: the owner checking Daily targets on Today, Diet Plan or a recipe.
  Why: Fiber shows "x / y g" with a bar; the other three showed grams only.

  Background:
    Given Protein Powder has 50 g protein, 10 g carbs and 5 g fat per 100 g, and Rolled Oats 12 g protein, 68.5 g carbs and 9.5 g fat per 100 g
    And the active plan has Brunch with 300 g Protein Powder and 50 g Rolled Oats, and Dinner with 102 g Protein Powder
    And the plan plans 207 g protein, 74.45 g carbs and 24.85 g fat

  Scenario: Each row shows eaten over the plan's planned grams
    Given Brunch is ticked
    When I open Daily targets for today
    Then Protein reads 156 / 207 g, Carbohydrates 64.25 / 74.45 g and Fat 19.75 / 24.85 g
    And all four rows are closed until tapped

  Scenario: Extra foods add to what was eaten and the target does not move
    Given Brunch is ticked and an Extra adds 36 g Protein Powder
    When I open Daily targets for today
    Then Protein reads 174 / 207 g
    And the Protein list shows Protein Powder 150 g (Brunch), Rolled Oats 6 g (Brunch), then Protein Powder 18 g (Extras)

  Scenario: Fat shows its calorie bracket
    When I open Daily targets for today
    Then Fat has the caption "bracket 30–52 g (20–35% of calories)"
    And Protein and Carbohydrates have no caption

  Scenario: Planned daily targets are full bars
    When I open Planned daily targets for today
    Then Protein reads 207 / 207 g, Carbohydrates 74.45 / 74.45 g and Fat 24.85 / 24.85 g

  Scenario: A plan with none of a nutrient shows grams only
    Given the plan holds only a food with no fat
    When I open Daily targets for today
    Then Fat shows its grams with no target, no bar and no caption

  Scenario: No active plan keeps the grams-only look
    Given there is no active plan and an Extra adds 36 g Protein Powder
    When I open Daily targets for today
    Then Protein, Carbohydrates and Fat show grams only, with no target and no caption

  Scenario: A recipe has no target
    When I evaluate a recipe's profile
    Then its Protein, Carbohydrates and Fat rows show grams only
